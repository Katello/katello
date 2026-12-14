import React, { useState, useEffect, useMemo } from 'react';
import PropTypes from 'prop-types';
import { isEqual, sortBy, capitalize } from 'lodash';
import { shallowEqual, useSelector, useDispatch } from 'react-redux';
import { Link, useHistory } from 'react-router-dom';
import {
  Label, LabelGroup, Tooltip,
  Form,
  ActionGroup,
  Flex,
  FlexItem,
  Tabs,
  Tab,
  TabTitleText,
  Button,
  DatePicker,
  Bullseye,
  Divider,
  Content,
} from '@patternfly/react-core';
import { CheckboxSelect, SimpleSelect } from '@patternfly/react-templates';
import { OutlinedQuestionCircleIcon } from '@patternfly/react-icons';
import { translate as __ } from 'foremanReact/common/I18n';
import { selectCVFilterDetails } from '../ContentViewDetailSelectors';
import AffectedRepositoryTable from './AffectedRepositories/AffectedRepositoryTable';
import { editCVFilterRule } from '../ContentViewDetailActions';
import { hasPermission } from '../../helpers';
import { CONTENT_VIEW_NEEDS_PUBLISH } from '../../ContentViewsConstants';

export const dateFormat = date => `${(date.getMonth() + 1).toString().padStart(2, '0')}/${date.getDate().toString().padStart(2, '0')}/${date.getFullYear()}`;

export const convertAPIDateToUIFormat = (dateString) => {
  if (!dateString || dateString === '') return '';
  const dateTZ = new Date(dateString);
  dateTZ.setMinutes(dateTZ.getMinutes() + dateTZ.getTimezoneOffset());
  return dateFormat(dateTZ);
};

export const dateParse = (date) => {
  if (!date || date === '') return new Date();
  const split = date.split('/');
  if (split.length !== 3) {
    return undefined;
  }
  const [month, day, year] = split;
  return new Date(`${year}-${month.padStart(2, '0')}-${day.padStart(2, '0')}T12:00:00Z`);
};

export const isValidDate = date => date instanceof Date && !Number.isNaN(date.getTime());

const CVErrataDateFilterContent = ({
  cvId, filterId, inclusion, showAffectedRepos, setShowAffectedRepos, details,
}) => {
  const { push } = useHistory();
  const filterDetails = useSelector(state =>
    selectCVFilterDetails(state, cvId, filterId), shallowEqual);
  const { repositories = [], rules } = filterDetails;
  const [{
    id,
    types,
    allow_other_types: ruleAllowOtherTypes,
    start_date: ruleStartDate,
    end_date: ruleEndDate,
    date_type: ruleDateType,
  } = {}] = rules;
  const { permissions } = details;
  const [startDate, setStartDate] = useState(convertAPIDateToUIFormat(ruleStartDate));
  const [endDate, setEndDate] = useState(convertAPIDateToUIFormat(ruleEndDate));
  const [dateType, setDateType] = useState(ruleDateType);
  const dispatch = useDispatch();
  const [activeTabKey, setActiveTabKey] = useState(0);
  const [startEntry, setStartEntry] = useState(false);
  const [endEntry, setEndEntry] = useState(false);

  const getInitialSelectedTypes = () => {
    if (!types) {
      return ['other'];
    }
    if (ruleAllowOtherTypes) {
      return [...types, 'other'];
    }
    return types;
  };

  const [selectedTypes, setSelectedTypes] = useState(getInitialSelectedTypes());

  const onSave = () => {
    dispatch(editCVFilterRule(
      filterId,
      {
        id,
        content_view_filter_id: filterId,
        start_date: startDate && startDate !== '' ? dateParse(startDate) : null,
        end_date: endDate && endDate !== '' ? dateParse(endDate) : null,
        types: selectedTypes.filter(e => e !== 'other'),
        date_type: dateType,
        allow_other_types: selectedTypes.includes('other'),
      },
      () => {
        dispatch({ type: CONTENT_VIEW_NEEDS_PUBLISH });
        push('/filters');
      },
    ));
  };

  const resetFilters = () => {
    setStartDate(convertAPIDateToUIFormat(ruleStartDate));
    setEndDate(convertAPIDateToUIFormat(ruleEndDate));
    setDateType(ruleDateType);
    setSelectedTypes(getInitialSelectedTypes());
  };

  const onTypeSelect = (selection) => {
    if (selectedTypes.includes(selection)) {
      // If the selection is the only selection remaining, do not allow it to be removed
      if (selectedTypes.length === 1) return;

      // Filter out the current selection to deselect it
      setSelectedTypes(selectedTypes.filter(e => e !== selection));
    } else {
      // Add the selection to the selected types
      setSelectedTypes([...selectedTypes, selection]);
    }
  };

  const canEdit = hasPermission(permissions, 'edit_content_views');
  const isOnlySelectedType = type => selectedTypes.length === 1 && selectedTypes.includes(type);

  const errataTypeOptions = useMemo(() => [
    { value: 'security', content: __('Security') },
    { value: 'enhancement', content: __('Enhancement') },
    { value: 'bugfix', content: __('Bugfix') },
    { value: 'other', content: __('Other') },
  ].map(option => ({
    ...option,
    selected: selectedTypes.includes(option.value),
    isDisabled: (selectedTypes.length === 1 && selectedTypes.includes(option.value)) || !canEdit,
  })), [selectedTypes, canEdit]);

  const dateTypeOptions = useMemo(() => [
    { value: 'issued', content: __('Issued from'), selected: dateType === 'issued' },
    { value: 'updated', content: __('Updated from'), selected: dateType === 'updated' },
  ], [dateType]);

  const saveDisabled = !isValidDate(dateParse(startDate)) || !isValidDate(dateParse(endDate)) ||
    (
      isEqual(convertAPIDateToUIFormat(ruleStartDate), startDate) &&
      isEqual(convertAPIDateToUIFormat(ruleEndDate), endDate) &&
      isEqual(sortBy(getInitialSelectedTypes()), sortBy(selectedTypes)) &&
      isEqual(ruleDateType, dateType)
    );

  useEffect(() => {
    if (!repositories.length && showAffectedRepos) {
      setActiveTabKey(1);
    } else {
      setActiveTabKey(0);
    }
  }, [showAffectedRepos, repositories.length]);

  const tabTitle = inclusion ? __('Included errata') : __('Excluded errata');
  const invalidDateFormat = __('Enter a valid date: MM/DD/YYYY');

  return (
    <Tabs
      className="margin-0-24"
      ouiaId="errata-date-filter-tabs"
      activeKey={activeTabKey}
      onSelect={(_event, eventKey) => setActiveTabKey(eventKey)}
    >
      <Tab
        ouiaId="errata-date-filter-form-tab"
        eventKey={0}
        title={<TabTitleText>{tabTitle}</TabTitleText>}
      >
        <div className="margin-24">
          <Form onSubmit={(e) => {
            e.preventDefault();
            onSave();
          }}
          >
            <Flex flex={{ default: 'inlineFlex' }}>
              <FlexItem span={2}>
                <CheckboxSelect
                  toggleProps={{ ouiaId: 'errata-type-selector' }}
                  initialOptions={errataTypeOptions}
                  onSelect={(_event, selection) => onTypeSelect(selection)}
                  toggleContent={__('Errata type')}
                />
              </FlexItem>
              <FlexItem span={1} spacer={{ default: 'spacerNone' }}>
                {(selectedTypes.length === 1) &&
                  <Tooltip
                    position="top"
                    content={
                      __('At least one errata type option needs to be selected.')
                    }
                  >
                    <OutlinedQuestionCircleIcon />
                  </Tooltip>
                }
              </FlexItem>
              <Divider orientation={{ default: 'vertical' }} />
              <FlexItem span={2} spacer={{ default: 'spacerNone' }}>
                <SimpleSelect
                  initialOptions={dateTypeOptions}
                  onSelect={(_event, selection) => setDateType(selection)}
                  toggleProps={{ ouiaId: 'date_type_selector', id: 'date_type_selector', 'aria-label': 'date_type_selector' }}
                  isDisabled={!canEdit}
                />
              </FlexItem>
              <FlexItem span={2} spacer={{ default: 'spacerNone' }}>
                <Bullseye
                  onFocus={() => setStartEntry(true)}
                  onBlur={() => setStartEntry(false)}
                >
                  <DatePicker
                    aria-label="start_date_input"
                    value={startDate}
                    invalidFormatText={invalidDateFormat}
                    dateFormat={dateFormat}
                    onChange={(e, val) => setStartDate(val)}
                    dateParse={dateParse}
                    placeholder={startEntry ? 'MM/DD/YYYY' : __('Start date')}
                    isDisabled={!hasPermission(permissions, 'edit_content_views')}
                  />
                </Bullseye>
              </FlexItem>
              <FlexItem spacer={{ default: 'spacerNone' }}>
                <Bullseye style={{ padding: '0 5px' }}>
                  <Content component="p" ouiaId="to-text">{__('to')}</Content>
                </Bullseye>
              </FlexItem>
              <FlexItem span={2}>
                <Bullseye
                  onFocus={() => setEndEntry(true)}
                  onBlur={() => setEndEntry(false)}
                >
                  <DatePicker
                    aria-label="end_date_input"
                    value={endDate}
                    invalidFormatText={invalidDateFormat}
                    dateFormat={dateFormat}
                    onChange={(e, val) => setEndDate(val)}
                    dateParse={dateParse}
                    placeholder={endEntry ? 'MM/DD/YYYY' : __('End date')}
                    isDisabled={!hasPermission(permissions, 'edit_content_views')}
                  />
                </Bullseye>
              </FlexItem>
            </Flex>
            <Flex>
              <FlexItem>
                <LabelGroup data-ouia-component-id="chipgroup-type" categoryName={__('Type')}>
                  {selectedTypes.map(type => (
                    <Label
                      variant="outline"
                      data-ouia-component-id={type}
                      key={type}
                      onClose={isOnlySelectedType(type) || !canEdit ?
                        undefined : () => onTypeSelect(type)}
                    >
                      {capitalize(type)}
                    </Label>
                  ))}
                </LabelGroup>
              </FlexItem>
              <FlexItem>
                <LabelGroup
                  data-ouia-component-id="chip-issued"
                  categoryName={dateType === 'issued' ? __('Issued from') : __('Updated from')}
                >
                  <Label
                    variant="outline"
                    data-ouia-component-id="startDate"
                    key="startDate"
                    onClose={!startDate || !canEdit ? undefined : () => setStartDate('')}
                  >
                    {startDate || __('ANY')}
                  </Label>
                  {__('to')}
                  <Label
                    variant="outline"
                    data-ouia-component-id="startDate"
                    key="endDate"
                    onClose={!endDate || !canEdit ? undefined : () => setEndDate('')}
                  >
                    {endDate || __('ANY')}
                  </Label>
                </LabelGroup>
              </FlexItem>
              {hasPermission(permissions, 'edit_content_views') &&
                <FlexItem>
                  <Button
                    ouiaId="errata-date-reset-filters-button"
                    isDisabled={saveDisabled}
                    variant="link"
                    onClick={resetFilters}
                    isInline
                  >
                    {__('Reset filters')}
                  </Button>
                </FlexItem>
              }
            </Flex>
            {hasPermission(permissions, 'edit_content_views') &&
              <ActionGroup>
                <Button
                  ouiaId="save-filter-rule-button"
                  aria-label="save_filter_rule"
                  variant="primary"
                  isDisabled={saveDisabled}
                  type="submit"
                >
                  {__('Save')}
                </Button>
                <Link to={`/content_views/${cvId}#/filters`}>
                  <Button ouiaId="cancel-save-filter-rule-button" variant="link">
                    {__('Cancel')}
                  </Button>
                </Link>
              </ActionGroup>
            }
          </Form>
        </div>
      </Tab>
      {(repositories.length || showAffectedRepos) &&
        <Tab
          ouiaId="affected-repositories-tab"
          eventKey={1}
          title={<TabTitleText>{__('Affected repositories')}</TabTitleText>}
        >
          <div className="margin-24-0">
            <AffectedRepositoryTable cvId={cvId} filterId={filterId} repoType="yum" setShowAffectedRepos={setShowAffectedRepos} details={details} />
          </div>
        </Tab>}
    </Tabs>
  );
};

CVErrataDateFilterContent.propTypes = {
  cvId: PropTypes.oneOfType([PropTypes.string, PropTypes.number]),
  filterId: PropTypes.oneOfType([PropTypes.string, PropTypes.number]),
  inclusion: PropTypes.bool,
  showAffectedRepos: PropTypes.bool.isRequired,
  setShowAffectedRepos: PropTypes.func.isRequired,
  details: PropTypes.shape({
    permissions: PropTypes.shape({}),
  }).isRequired,
};

CVErrataDateFilterContent.defaultProps = {
  cvId: '',
  filterId: '',
  inclusion: false,
};
export default CVErrataDateFilterContent;
