import React, { useState } from 'react';
import PropTypes from 'prop-types';
import {
  Flex,
  Checkbox,
  Form,
  FormGroup,
  ActionGroup,
  Button,
  Card,
  CardTitle,
  CardBody,
  Tooltip,
} from '@patternfly/react-core';
import { Modal, ModalVariant } from '@patternfly/react-core/deprecated';
import { OutlinedQuestionCircleIcon } from '@patternfly/react-icons';
import { useDispatch } from 'react-redux';
import { translate as __ } from 'foremanReact/common/I18n';
import getContentViewDetails, { addComponent } from '../ContentViewDetailActions';
import { truncate } from '../../../../utils/helpers';
import ComponentContentViewVersionSelect from './ComponentContentViewVersionSelect';

const ComponentContentViewBulkAddModal = ({ cvId, rowsToAdd, onClose }) => {
  const dispatch = useDispatch();
  const versionSelect = {};
  const versionSelectedOption = {};
  const componentLatest = {};
  rowsToAdd.forEach((row) => {
    const { componentCvVersions: versions, componentCvName: name } = row;
    versionSelect[name] = versions;
    versionSelectedOption[name] = versions[0]?.id;
    componentLatest[name] = versions && versions?.length === 0;
  });
  const [selectedVersion, setSelectedVersion] = useState(versionSelectedOption);
  const [selectedComponentLatest, setSelectedComponentLatest] = useState(componentLatest);

  const bulkAddParams = () => rowsToAdd.map((row) => {
    const { componentCvId: id, componentCvName: name } = row;
    if (selectedComponentLatest[name]) {
      return { latest: true, content_view_id: id };
    }
    return { content_view_version_id: selectedVersion[name] };
  });

  const onSubmit = () => {
    dispatch(addComponent({
      compositeContentViewId: cvId,
      components: bulkAddParams(),
    }, () => dispatch(getContentViewDetails(cvId))));
    onClose();
  };

  return (
    <Modal
      title={__('Add content views')}
      variant={ModalVariant.large}
      ouiaId="add-content-views"
      isOpen
      description={__('Select available version of content views to use')}
      onClose={onClose}
      appendTo={document.body}
    >
      <Form onSubmit={(e) => {
        e.preventDefault();
        onSubmit();
      }}
      >
        {Object.keys(versionSelect).sort().map(componentCvName => (
          <Card
            ouiaId="componentCvName"
            aria-label="componentCvName"
            key={componentCvName}
          >
            <CardTitle aria-label={componentCvName}>{truncate(componentCvName)}</CardTitle>
            <CardBody>
              <FormGroup label={__('Version')} isRequired fieldId="version">
                <ComponentContentViewVersionSelect
                  versions={versionSelect[componentCvName]}
                  selected={selectedVersion[componentCvName]}
                  ouiaId="select-version"
                  isDisabled={versionSelect[componentCvName].length <= 1 ||
                      selectedComponentLatest[componentCvName]}
                  onSelect={(_event, value) =>
                    setSelectedVersion({ ...selectedVersion, ...{ [componentCvName]: value } })}
                  onClear={() =>
                    setSelectedVersion({ ...selectedVersion, ...{ [componentCvName]: null } })}
                  toggleProps={{
                    id: `horzontal-form-title-${componentCvName}`,
                    'aria-label': `version-select-${componentCvName}`,
                  }}
                />
              </FormGroup>
              <FormGroup style={{ marginTop: '1em' }}>
                <Flex style={{ display: 'inline-flex' }}>
                  <Checkbox
                    style={{ marginTop: 0 }}
                    id={`latest-${componentCvName}`}
                    ouiaId={`latest-${componentCvName}`}
                    name="latest"
                    label={__('Always update to latest version')}
                    isChecked={selectedComponentLatest[componentCvName]}
                    onChange={(_event, checked) => {
                      setSelectedComponentLatest({
                        ...selectedComponentLatest,
                        ...{ [componentCvName]: checked },
                      });
                      setSelectedVersion({
                        ...selectedVersion,
                        ...{ [componentCvName]: versionSelect[componentCvName][0]?.id },
                      });
                    }
                    }
                  />
                  <Tooltip
                    position="top"
                    content={
                      __('This content view will be automatically updated to the latest version.')
                    }
                  >
                    <OutlinedQuestionCircleIcon />
                  </Tooltip>
                </Flex>
              </FormGroup>
            </CardBody>
          </Card>
        ))}
        <ActionGroup>
          <Button
            ouiaId="add-components-modal-add"
            aria-label="add_components"
            variant="primary"
            type="submit"
            isDisabled={Object.keys(versionSelect).some(name =>
              !selectedComponentLatest[name] && !selectedVersion[name])}
          >
            {__('Add')}
          </Button>
          <Button ouiaId="add-components-modal-cancel" variant="link" onClick={onClose}>{__('Cancel')}</Button>
        </ActionGroup>
      </Form>
    </Modal >);
};

ComponentContentViewBulkAddModal.propTypes = {
  cvId: PropTypes.oneOfType([
    PropTypes.number,
    PropTypes.string,
  ]).isRequired,
  rowsToAdd: PropTypes.arrayOf(PropTypes.shape({})),
  onClose: PropTypes.func,
};

ComponentContentViewBulkAddModal.defaultProps = {
  rowsToAdd: [],
  onClose: null,
};

export default ComponentContentViewBulkAddModal;
