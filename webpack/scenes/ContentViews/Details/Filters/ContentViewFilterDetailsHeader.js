import React, { useState } from 'react';
import PropTypes from 'prop-types';
import { useHistory } from 'react-router-dom';
import { head } from 'lodash';
import {
  Split,
  SplitItem,
  Grid,
  GridItem,
  Content,
  ContentVariants,
  Label,
  Flex,
  FlexItem,
  Dropdown,
  DropdownItem,
  DropdownList,
  MenuToggle,
} from '@patternfly/react-core';
import { EllipsisVIcon } from '@patternfly/react-icons';
import { translate as __ } from 'foremanReact/common/I18n';
import { useDispatch } from 'react-redux';
import getContentViewDetails, {
  editCVFilter,
  deleteContentViewFilter,
} from '../ContentViewDetailActions';
import AffectedRepositorySelection from './AffectedRepositories/AffectedRepositorySelection';
import RepoIcon from '../Repositories/RepoIcon';
import { repoType } from '../../../../utils/helpers';
import { hasPermission } from '../../helpers';
import { typeName } from './ContentType';
import ActionableDetail from '../../../../components/ActionableDetail';
import { ArtifactsWithNoErrataRenderer } from './ArtifactsWithNoErrata';
import { CONTENT_VIEW_NEEDS_PUBLISH } from '../../ContentViewsConstants';

const ContentViewFilterDetailsHeader = ({
  cvId, filterId, filterDetails, setShowAffectedRepos, details,
}) => {
  const dispatch = useDispatch();
  const { push } = useHistory();
  const [currentAttribute, setCurrentAttribute] = useState('');
  const [loading, setLoading] = useState(false);
  const [dropDownOpen, setDropdownOpen] = useState(false);
  const {
    type, name, inclusion, description, rules,
  } = filterDetails;
  const { permissions } = details;
  const errataByDate = !!(type === 'erratum' && head(rules)?.types);
  const repositoryType = repoType(type);

  const displayedType = () => typeName(type, errataByDate);

  const onEdit = async (val, attribute) => {
    if (val === filterDetails[attribute]) return;
    setLoading(true);
    await dispatch(editCVFilter(
      filterId,
      { [attribute]: val },
      () => {
        setLoading(false);
        dispatch(getContentViewDetails(cvId));
      },
      () => setLoading(false),
    ));
  };

  const dropDownItems = [
    <DropdownItem
      key="delete"
      ouiaId="cv-filter-delete"
      onClick={() => {
        dispatch(deleteContentViewFilter(filterId, () => {
          dispatch({ type: CONTENT_VIEW_NEEDS_PUBLISH });
          push(`/content_views/${cvId}#/filters/`);
        }));
      }}
    >
      {__('Delete')}
    </DropdownItem>,
  ];

  const showArtifactsWithNoErrata = (type === 'rpm' || type === 'modulemd');
  return (
    <Grid className="margin-0-24">
      <GridItem span={9}>
        <Content>
          <ActionableDetail
            key={name} // This fixes a render issue with the initial value
            attribute="name"
            loading={loading && currentAttribute === 'name'}
            placeholder={__('Enter a name')}
            onEdit={onEdit}
            disabled={!hasPermission(permissions, 'edit_content_views')}
            value={name}
            component={ContentVariants.h2}
            currentAttribute={currentAttribute}
            setCurrentAttribute={setCurrentAttribute}
          />
        </Content>
        {showArtifactsWithNoErrata &&
          <Content style={{ padding: '12px 0 12px' }}>
            <ArtifactsWithNoErrataRenderer
              filterDetails={filterDetails}
            />
          </Content>
        }
        <Content style={{ padding: '12px 0 12px' }}>
          <ActionableDetail
            key={description} // This fixes a render issue with the initial value
            textArea
            attribute="description"
            loading={loading && currentAttribute === 'description'}
            placeholder={__('No description')}
            onEdit={onEdit}
            disabled={!hasPermission(permissions, 'edit_content_views')}
            value={description}
            currentAttribute={currentAttribute}
            setCurrentAttribute={setCurrentAttribute}
          />
        </Content>
      </GridItem>
      <GridItem span={3} style={{ float: 'right' }}>
        <Flex justifyContent={{ lg: 'justifyContentFlexEnd', sm: 'justifyContentFlexStart' }}>
          <FlexItem>
            <AffectedRepositorySelection
              cvId={cvId}
              filterId={filterId}
              setShowAffectedRepos={setShowAffectedRepos}
              disabled={!hasPermission(permissions, 'edit_content_views')}
            />
          </FlexItem>
          <FlexItem>
            <Dropdown
              containerOuiaId="cv-filter-actions-kebab"
              popperProps={{ position: 'right' }}
              isOpen={dropDownOpen}
              onSelect={() => setDropdownOpen(false)}
              onOpenChange={setDropdownOpen}
              toggle={toggleRef => (
                <MenuToggle
                  ref={toggleRef}
                  variant="plain"
                  id="toggle-dropdown"
                  style={{ marginLeft: 'auto' }}
                  aria-label="Actions"
                  onClick={() => setDropdownOpen(prev => !prev)}
                  isExpanded={dropDownOpen}
                  icon={<EllipsisVIcon />}
                />
              )}
            >
              <DropdownList>
                {dropDownItems}
              </DropdownList>
            </Dropdown>
          </FlexItem>
        </Flex>
      </GridItem>
      <GridItem span={10}>
        <Split hasGutter style={{ alignItems: 'baseline' }}>
          <SplitItem>
            <Label color="blue">{inclusion ? __('Include') : __('Exclude')}</Label>
          </SplitItem>
          <SplitItem>
            <RepoIcon type={repositoryType} />
          </SplitItem>
          <SplitItem>
            <Content ouiaId={`text-${displayedType()}`} component={ContentVariants.p}>
              {displayedType()}
            </Content>
          </SplitItem>
        </Split>
      </GridItem>
    </Grid>
  );
};

ContentViewFilterDetailsHeader.propTypes = {
  cvId: PropTypes.oneOfType([PropTypes.string, PropTypes.number]),
  filterId: PropTypes.oneOfType([PropTypes.string, PropTypes.number]),
  filterDetails: PropTypes.shape({
    name: PropTypes.string,
    type: PropTypes.string,
    inclusion: PropTypes.bool,
    description: PropTypes.string,
    rules: PropTypes.arrayOf(PropTypes.shape({ types: PropTypes.arrayOf(PropTypes.string) })),
  }).isRequired,
  setShowAffectedRepos: PropTypes.func.isRequired,
  details: PropTypes.shape({
    permissions: PropTypes.shape({}),
  }).isRequired,
};

ContentViewFilterDetailsHeader.defaultProps = {
  cvId: '',
  filterId: '',
};

export default ContentViewFilterDetailsHeader;
